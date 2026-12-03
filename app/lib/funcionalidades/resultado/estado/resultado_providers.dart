import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/supabase.dart';
import '../dados/resultado_repositorio.dart';

final resultadoRepositorioProvider = Provider<ResultadoRepositorio>((ref) {
  final cliente = ref.watch(supabaseProvider);
  return ResultadoRepositorio((nome, params) => cliente.rpc(nome, params: params));
});

/// Fonte de hora atual (sobrescrita em testes de widget da contagem regressiva).
final agoraResultadoProvider = Provider<DateTime Function()>((ref) => DateTime.now);

void _assinarBroadcastResultado(Ref ref, String bolaoId) {
  SupabaseClient cliente;
  try {
    cliente = ref.read(supabaseProvider);
  } catch (_) {
    // Em testes com provider sobrescrito sem Supabase inicializado, não abre canal Realtime.
    return;
  }
  final canal = cliente.channel(
    'bolao:$bolaoId',
    opts: const RealtimeChannelConfig(private: true),
  );
  canal
      .onBroadcast(
        event: 'resultado',
        callback: (_) => ref.invalidate(resultadoBolaoProvider(bolaoId)),
      )
      .subscribe();
  ref.onDispose(() {
    cliente.removeChannel(canal);
  });
}

final resultadoBolaoProvider = FutureProvider.family<ResultadoBolao, String>((ref, bolaoId) {
  _assinarBroadcastResultado(ref, bolaoId);
  return ref.read(resultadoRepositorioProvider).ler(bolaoId);
});
