import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../nucleo/supabase.dart';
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
  );
});

final pixCotaProvider = FutureProvider.family<PixCota, String>((ref, reservaId) {
  return ref.read(pagamentosRepositorioProvider).gerarPix(reservaId, '$reservaId-v1');
});

final pessoasProvider =
    FutureProvider.family<Map<String, dynamic>, ({String bolaoId, String filtro})>((ref, args) {
  return ref.read(pagamentosRepositorioProvider).listarPessoas(args.bolaoId, filtro: args.filtro);
});
