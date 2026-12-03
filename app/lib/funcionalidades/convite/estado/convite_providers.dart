import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/estado/sessao.dart';
import '../dados/convite_repositorio.dart';

export '../dados/convite_repositorio.dart';

/// Convite pelo código normalizado. Relê ao entrar/sair da conta (minha_situacao muda); a tela
/// recarrega a cada 30 s enquanto aberta.
final conviteProvider = FutureProvider.autoDispose.family<ResumoConvite, String>(
  (ref, codigo) {
    ref.watch(sessaoProvider);
    return ref.watch(conviteRepositorioProvider).obter(codigo);
  },
  retry: (_, _) => null,
);
