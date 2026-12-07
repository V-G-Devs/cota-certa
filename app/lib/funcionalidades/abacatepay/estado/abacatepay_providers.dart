import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../dados/abacatepay_repositorio.dart';

/// Se o usuário está no beta do AbacatePay (recurso ligado e convite ativo).
final abacatepayBetaProvider = FutureProvider<bool>((ref) => ref.watch(abacatepayRepositorioProvider).noBeta());

final minhaConexaoProvider = FutureProvider<ConexaoAbacatePay?>(
  (ref) => ref.watch(abacatepayRepositorioProvider).minhaConexao(),
);
