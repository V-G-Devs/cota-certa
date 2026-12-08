import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase.dart';

/// Assina o evento [evento] do canal privado `bolao:<bolaoId>` e devolve a função que cancela.
typedef AssinarBroadcastBolao = void Function() Function(
  String bolaoId,
  String evento,
  void Function() aoReceber,
);

/// Assinatura real pelo Supabase Realtime. Testes sobrescrevem para disparar o aviso à mão.
final assinarBroadcastBolaoProvider = Provider<AssinarBroadcastBolao>((ref) {
  return (bolaoId, evento, aoReceber) {
    SupabaseClient cliente;
    try {
      cliente = ref.read(supabaseProvider);
    } catch (_) {
      // Testes com repositório falso não inicializam o Supabase: sem canal Realtime.
      return () {};
    }
    final canal = cliente.channel(
      'bolao:$bolaoId',
      opts: const RealtimeChannelConfig(private: true),
    );
    canal.onBroadcast(event: evento, callback: (_) => aoReceber()).subscribe();
    return () {
      cliente.removeChannel(canal);
    };
  };
});

/// Recarrega o provider que chamou quando chega o aviso [evento] do bolão.
///
/// Usa `ref.invalidateSelf()`: invalidar o próprio provider pelo nome gera
/// `A provider cannot depend on itself` no Riverpod 3 e o tempo real para (PGX-413).
void recarregarComBroadcast(Ref ref, String bolaoId, String evento) {
  final cancelar = ref.read(assinarBroadcastBolaoProvider)(bolaoId, evento, () {
    if (ref.mounted) ref.invalidateSelf();
  });
  ref.onDispose(cancelar);
}
