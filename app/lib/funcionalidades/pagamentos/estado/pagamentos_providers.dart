import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/supabase.dart';
import '../../auth/estado/sessao.dart';
import '../dados/modelos.dart';
import '../dados/pagamentos_repositorio.dart';

final pagamentosRepositorioProvider = Provider<PagamentosRepositorio>((ref) {
  final cliente = ref.watch(supabaseProvider);
  return PagamentosRepositorio(
    (nome, params) => cliente.rpc(nome, params: params),
    (reservaId, chaveRepeticao) async {
      final res = await cliente.functions.invoke(
        'gerar_pix_cota',
        body: {'reserva_id': reservaId, 'chave_repeticao': chaveRepeticao},
      );
      return Map<String, dynamic>.from(res.data as Map);
    },
    (bolaoId) {
      // Canal privado `bolao:<id>` (política de membros da F08); fecha quando ninguém mais ouve.
      late final StreamController<String> controle;
      RealtimeChannel? canal;
      controle = StreamController<String>.broadcast(
        onListen: () {
          canal = cliente.channel('bolao:$bolaoId', opts: const RealtimeChannelConfig(private: true))
            ..onBroadcast(
              event: 'pagamento_atualizado',
              callback: (p) {
                final id = p['pagamento_id'] ?? (p['payload'] is Map ? (p['payload'] as Map)['pagamento_id'] : null);
                controle.add(id is String ? id : '');
              },
            ).subscribe();
        },
        onCancel: () {
          if (canal != null) cliente.removeChannel(canal!);
          canal = null;
        },
      );
      return controle.stream;
    },
  );
});

final pixCotaProvider = FutureProvider.family<PixCota, String>((ref, reservaId) {
  observarUsuario(ref);
  return ref.read(pagamentosRepositorioProvider).gerarPix(reservaId, '$reservaId-v1');
});

/// Reserva a pagar de quem está logado; a Carteira usa para voltar ao Pix (PGX-462).
final minhaReservaPendenteProvider = FutureProvider.autoDispose.family<String?, String>((ref, bolaoId) {
  observarUsuario(ref);
  return ref.read(pagamentosRepositorioProvider).minhaReservaPendente(bolaoId);
});

final pessoasProvider = FutureProvider.family<Map<String, dynamic>, ({String bolaoId, String filtro})>((ref, args) {
  observarUsuario(ref);
  return ref.read(pagamentosRepositorioProvider).listarPessoas(args.bolaoId, filtro: args.filtro);
});

/// Estado do pagamento da reserva (D02): lê na abertura e relê a cada Broadcast `pagamento_atualizado`.
final estadoPagamentoProvider = StreamProvider.autoDispose
    .family<EstadoPagamento, ({String bolaoId, String reservaId})>((ref, args) async* {
      final repo = ref.read(pagamentosRepositorioProvider);
      yield await repo.estadoPagamentoReserva(args.reservaId);
      await for (final _ in repo.mudancasPagamento(args.bolaoId)) {
        yield await repo.estadoPagamentoReserva(args.reservaId);
      }
    });

/// D04 no modo automático: recebido pelo AbacatePay menos taxas e alerta de webhook.
final resumoAbacatePayProvider = FutureProvider.autoDispose.family<ResumoAbacatePay, String>((ref, bolaoId) {
  return ref.read(pagamentosRepositorioProvider).lerResumoAbacatePay(bolaoId);
});
