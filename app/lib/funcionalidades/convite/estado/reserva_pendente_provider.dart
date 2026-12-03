import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../dados/modelos_convite.dart';

/// Chave de idempotência de uma tela de reserva (uuid v4). Nasce com a tela e se repete nos
/// reenvios (toque duplo, rede que caiu): o servidor devolve a mesma reserva.
String chaveIdempotenciaReserva() => const Uuid().v4();

/// Formulário de C03 guardado durante o login. Ao voltar com sessão, C03 envia uma vez e limpa.
class ReservaPendenteNotifier extends Notifier<PedidoReserva?> {
  ReservaPendenteNotifier({this.inicial});
  final PedidoReserva? inicial;

  @override
  PedidoReserva? build() => inicial;

  void guardar(PedidoReserva p) => state = p;

  /// Devolve o pedido do [codigo] e limpa; `null` se não há pedido desse convite.
  PedidoReserva? consumir(String codigo) {
    final p = state;
    if (p == null || p.codigo != codigo) return null;
    state = null;
    return p;
  }
}

final reservaPendenteProvider =
    NotifierProvider<ReservaPendenteNotifier, PedidoReserva?>(ReservaPendenteNotifier.new);

/// Formulário de C04 guardado durante o login (lista de espera ou pedido de aprovação).
class FilaPendenteNotifier extends Notifier<PedidoFila?> {
  @override
  PedidoFila? build() => null;

  void guardar(PedidoFila p) => state = p;

  PedidoFila? consumir(String codigo) {
    final p = state;
    if (p == null || p.codigo != codigo) return null;
    state = null;
    return p;
  }
}

final filaPendenteProvider = NotifierProvider<FilaPendenteNotifier, PedidoFila?>(FilaPendenteNotifier.new);
