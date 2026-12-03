import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../dados/painel_repositorio.dart';

export '../dados/painel_repositorio.dart' show PainelBolao, PainelRepositorio, painelRepositorioProvider;

/// Painel do organizador (A06). A tela recarrega ao voltar ao foco e a cada 30 s (o Realtime
/// por Broadcast entra na F06).
final painelProvider = FutureProvider.autoDispose.family<PainelBolao, String>(
  (ref, bolaoId) => ref.watch(painelRepositorioProvider).painel(bolaoId),
  retry: (_, _) => null,
);
