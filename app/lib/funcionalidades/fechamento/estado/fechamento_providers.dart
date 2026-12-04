import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/supabase.dart';
import '../../auth/estado/sessao.dart';
import '../../pagamentos/estado/pagamentos_providers.dart';
import '../dados/devolucoes_repositorio.dart';
import '../dados/fechamento_repositorio.dart';
import '../dados/modelos.dart';

final fechamentoRepositorioProvider = Provider<FechamentoRepositorio>((ref) {
  final cliente = ref.watch(supabaseProvider);
  return FechamentoRepositorio((nome, params) => cliente.rpc(nome, params: params));
});

/// Indica se o aparelho está conectado (sobrescrito em testes para simular offline).
final fechamentoConectadoProvider = Provider<bool>((ref) => true);

/// Assina o Broadcast `fechamento` no canal privado `bolao:<id>` para invalidar a candidata.
void _assinarBroadcastFechamento(Ref ref, String bolaoId) {
  SupabaseClient cliente;
  try {
    cliente = ref.read(supabaseProvider);
  } catch (_) {
    // Em testes com repositório falso sem Supabase inicializado, não abre canal Realtime.
    return;
  }
  final canal = cliente.channel(
    'bolao:$bolaoId',
    opts: const RealtimeChannelConfig(private: true),
  );
  canal
      .onBroadcast(
        event: 'fechamento',
        callback: (_) => ref.invalidate(fechamentoProvider(bolaoId)),
      )
      .subscribe();
  ref.onDispose(() {
    cliente.removeChannel(canal);
  });
}

final fechamentoProvider = FutureProvider.autoDispose.family<Fechamento, String>((ref, bolaoId) {
  _assinarBroadcastFechamento(ref, bolaoId);
  return ref.read(fechamentoRepositorioProvider).ler(bolaoId);
});

final listaSeladaProvider = FutureProvider.autoDispose.family<ListaSelada, String>((ref, bolaoId) {
  return ref.read(fechamentoRepositorioProvider).lerListaSelada(bolaoId);
});

final devolucoesRepositorioProvider = Provider<DevolucoesRepositorio>((ref) {
  final cliente = ref.watch(supabaseProvider);
  final pagamentos = ref.watch(pagamentosRepositorioProvider);
  return DevolucoesRepositorio(
    (nome, params) => cliente.rpc(nome, params: params),
    pagamentos,
  );
});

final devolucoesProvider = FutureProvider.autoDispose.family<List<Devolucao>, String>((ref, bolaoId) {
  final usuario = ref.watch(sessaoProvider.select((sessao) => sessao?.user.id));
  if (usuario == null) return const [];
  return ref.read(devolucoesRepositorioProvider).ler(bolaoId);
}, retry: (_, _) => null);
