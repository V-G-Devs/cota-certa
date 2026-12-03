import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../funcionalidades/auth/estado/sessao.dart';
import '../funcionalidades/auth/telas/entrar_tela.dart';
import '../nucleo/supabase.dart';
import '../nucleo/tela_sem_configuracao.dart';
import '../nucleo/tema.dart';
import 'resultado/tela_x09_resultado.dart';

// Ponto de entrada separado do painel interno da equipe (X09), fora do go_router do app.
// Build: flutter build web -t lib/painel/main_painel.dart --output build/painel
const _url = String.fromEnvironment('SUPABASE_URL');
const _chavePublica = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();
  if (_url.isEmpty || _chavePublica.isEmpty) {
    runApp(const MaterialApp(home: TelaSemConfiguracao()));
    return;
  }
  await Supabase.initialize(url: _url, publishableKey: _chavePublica);
  runApp(const ProviderScope(child: AppPainelEquipe()));
}

class AppPainelEquipe extends ConsumerWidget {
  const AppPainelEquipe({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'Cota Certa · Painel da equipe',
      theme: temaCotaCerta(),
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const _RaizPainel(),
    );
  }
}

final _concursoAtualProvider = FutureProvider<({String id, String nome})?>((ref) async {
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
    final sessao = ref.watch(sessaoProvider);
    if (sessao == null) {
      return const EntrarTela();
    }
    final concurso = ref.watch(_concursoAtualProvider);
    return concurso.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (_, _) => const Scaffold(
        body: Center(child: Text('Não foi possível carregar o concurso.')),
      ),
      data: (c) {
        if (c == null) {
          return const Scaffold(
            body: Center(child: Text('Nenhum concurso cadastrado.')),
          );
        }
        return TelaX09Resultado(concursoId: c.id, tituloConcurso: c.nome);
      },
    );
  }
}
