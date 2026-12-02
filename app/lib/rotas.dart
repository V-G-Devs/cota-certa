import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'funcionalidades/entrada/telas/tela_abertura.dart';
import 'nucleo/tela_nao_encontrada.dart';

/// Rotas do app. Cada fase acrescenta as suas (02-frontend.md §2).
final rotasProvider = Provider<GoRouter>((ref) {
  final rotas = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(path: '/', builder: (context, state) => const TelaAbertura()),
    ],
    errorBuilder: (context, state) => const TelaNaoEncontrada(),
  );
  ref.onDispose(rotas.dispose);
  return rotas;
});
