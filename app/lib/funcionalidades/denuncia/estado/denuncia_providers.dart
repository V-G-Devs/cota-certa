import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../dados/denuncia_repositorio.dart';

final denunciaRepositorioProvider = Provider<DenunciaRepositorio>(
  (ref) => DenunciaRepositorio(ref),
);

final meusProtocolosProvider =
    FutureProvider.family<List<ProtocoloDenuncia>, String>(
      (ref, bolaoId) =>
          ref.watch(denunciaRepositorioProvider).meusProtocolos(bolaoId),
    );
