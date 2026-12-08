import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../funcionalidades/auth/estado/sessao.dart';
import '../funcionalidades/auth/telas/codigo_tela.dart';
import '../funcionalidades/auth/telas/entrar_tela.dart';
import '../nucleo/erros.dart';
import '../nucleo/supabase.dart';
import '../nucleo/tela_sem_configuracao.dart';
import '../nucleo/tema.dart';
import 'mfa/tela_mfa.dart';
import 'ocorrencias/painel_ocorrencias_repositorio.dart';
import 'ocorrencias/tela_x06_fila.dart';
import 'ocorrencias/tela_x06_ocorrencia.dart';
import 'resultado/tela_x09_resultado.dart';

// Ponto de entrada separado do painel interno da equipe (X09), fora do go_router do app.
// Build: flutter build web -t lib/painel/main_painel.dart --output build/painel
const _url = String.fromEnvironment('SUPABASE_URL');
const _chavePublica = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();
  GoRouter.optionURLReflectsImperativeAPIs = true; // PGX-415
  if (_url.isEmpty || _chavePublica.isEmpty) {
    runApp(const MaterialApp(home: TelaSemConfiguracao()));
    return;
  }
  await Supabase.initialize(url: _url, publishableKey: _chavePublica);
  runApp(const ProviderScope(retry: politicaDeRetry, child: AppPainelEquipe()));
}

class AppPainelEquipe extends ConsumerWidget {
  const AppPainelEquipe({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Cota Certa · Painel da equipe',
      theme: temaCotaCerta(),
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: ref.watch(rotasPainelProvider),
    );
  }
}

final painelAal2Provider = Provider<bool>((ref) {
  if (ref.watch(sessaoProvider) == null) return false;
  final auth = ref.watch(authProvider);
  try {
    return auth.mfa.getAuthenticatorAssuranceLevel().currentLevel ==
        AuthenticatorAssuranceLevels.aal2;
  } on FormatException {
    return false;
  }
});

String _destinoPainel(String? destino) {
  final uri = destino == null ? null : Uri.tryParse(destino);
  if (uri == null ||
      uri.hasAuthority ||
      uri.hasScheme ||
      uri.path.contains('\\')) {
    return '/';
  }
  final caminho = uri.path;
  return caminho == '/' ||
          caminho == '/resultado' ||
          caminho == '/ocorrencias' ||
          RegExp(r'^/ocorrencias/[a-zA-Z0-9-]+$').hasMatch(caminho)
      ? caminho
      : '/';
}

class _ReavaliarPainel extends ChangeNotifier {
  void avisar() => notifyListeners();
}

final rotasPainelProvider = Provider<GoRouter>((ref) {
  final reavaliar = _ReavaliarPainel();
  ref.listen(sessaoProvider, (_, _) => reavaliar.avisar());
  ref.listen(painelAal2Provider, (_, _) => reavaliar.avisar());
  ref.onDispose(reavaliar.dispose);
  final router = GoRouter(
    refreshListenable: reavaliar,
    redirect: (_, state) {
      final rota = state.uri.path;
      final entrada = rota == '/entrar' || rota == '/entrar/codigo';
      final fluxo = rota == '/entrar/codigo'
          ? ref.read(fluxoLoginProvider)
          : null;
      final destino = _destinoPainel(
        fluxo?.redirectTo ?? state.uri.queryParameters['redirectTo'] ?? rota,
      );
      final volta = Uri.encodeComponent(destino);
      if (ref.read(sessaoProvider) == null) {
        return entrada ? null : '/entrar?redirectTo=$volta';
      }
      if (!ref.read(painelAal2Provider)) {
        return rota == '/mfa' ? null : '/mfa?redirectTo=$volta';
      }
      return entrada || rota == '/mfa' ? destino : null;
    },
    routes: [
      GoRoute(path: '/', builder: (_, _) => const _RaizPainel()),
      GoRoute(path: '/resultado', builder: (_, _) => const _RaizPainel()),
      GoRoute(
        path: '/entrar',
        builder: (_, state) => EntrarTela(
          redirectTo: _destinoPainel(state.uri.queryParameters['redirectTo']),
        ),
      ),
      GoRoute(
        path: '/entrar/codigo',
        builder: (_, _) => const CodigoTela(verificarAceites: false),
      ),
      GoRoute(
        path: '/mfa',
        builder: (_, _) =>
            TelaMfa(key: ValueKey(ref.read(sessaoProvider)?.user.id)),
      ),
      GoRoute(path: '/ocorrencias', builder: (_, _) => const TelaX06Fila()),
      GoRoute(
        path: '/ocorrencias/:id',
        builder: (_, state) => TelaX06Ocorrencia(
          key: ValueKey((
            ref.read(sessaoProvider)?.user.id,
            state.pathParameters['id'],
          )),
          id: state.pathParameters['id']!,
          prioridadeInicial: (state.extra as ItemFila?)?.prioridade,
        ),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

final _concursoAtualProvider = FutureProvider<({String id, String nome})?>((
  ref,
) async {
  final cliente = ref.watch(supabaseProvider);
  final linha = await cliente
      .from('concurso')
      .select('id, nome')
      .eq('modalidade', 'megasena')
      .order('sorteio_previsto_em', ascending: false)
      .limit(1)
      .maybeSingle();
  if (linha == null) return null;
  return (id: linha['id'] as String, nome: linha['nome'] as String);
});

class _RaizPainel extends ConsumerWidget {
  const _RaizPainel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final concurso = ref.watch(_concursoAtualProvider);
    return concurso.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (_, _) => const Scaffold(
        body: Center(child: Text('Não foi possível carregar o concurso.')),
      ),
      data: (c) {
        if (c == null) {
          return const Scaffold(
            body: Center(child: Text('Nenhum concurso cadastrado.')),
          );
        }
        return TelaX09Resultado(
          concursoId: c.id,
          tituloConcurso: c.nome,
          abrirOcorrencias: () => context.go('/ocorrencias'),
        );
      },
    );
  }
}
