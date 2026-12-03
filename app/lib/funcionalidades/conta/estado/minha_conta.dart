import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../nucleo/supabase.dart';
import '../../auth/estado/sessao.dart';
import '../dados/conta_repositorio.dart';
import '../dados/modelos.dart';

final contaRepositorioProvider = Provider<ContaRepositorio>((ref) {
  final cliente = ref.watch(supabaseProvider);
  return ContaRepositorio((nome, params) => cliente.rpc(nome, params: params));
});

/// Conta de quem está logado; `null` sem sessão. Recarrega quando a sessão muda (troca de
/// usuário). Sem nova tentativa automática: o erro aparece na tela, que oferece "Tentar de novo".
final minhaContaProvider = FutureProvider<MinhaConta?>((ref) async {
  final sessao = ref.watch(sessaoProvider.select((s) => s?.user.id));
  if (sessao == null) return null;
  return ref.watch(contaRepositorioProvider).lerMinhaConta();
}, retry: (_, _) => null);

/// Recursos do login (WhatsApp só se a comparação aprovar, D-13.19).
final recursosLoginProvider = FutureProvider<RecursosLogin>(
  (ref) => ref.watch(contaRepositorioProvider).lerRecursosLogin(),
);

/// Termos de uso e política de privacidade vigentes (lidos também sem login).
/// Relido quando a sessão muda ("aceito" depende de quem está logado).
final documentosVigentesProvider = FutureProvider<List<DocumentoVigente>>(
  (ref) {
    ref.watch(sessaoProvider.select((s) => s?.user.id));
    return ref.watch(contaRepositorioProvider).lerDocumentosVigentes();
  },
  retry: (_, _) => null,
);
