import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/supabase.dart';
import '../../avisos/estado/avisos_providers.dart';
import '../../avisos/navegador/notificacao_navegador.dart';
import '../dados/autenticacao_repositorio.dart';

final authProvider = Provider<GoTrueClient>((ref) => ref.watch(supabaseProvider).auth);

/// Sessão atual. Começa síncrona com `currentSession` (o redirecionamento não espera) e segue
/// `onAuthStateChange` (login, renovação, saída).
class SessaoNotifier extends Notifier<Session?> {
  @override
  Session? build() {
    final auth = ref.watch(authProvider);
    final sub = auth.onAuthStateChange.listen((e) => state = e.session);
    ref.onDispose(sub.cancel);
    return auth.currentSession;
  }

  /// Publica a sessão que acabou de nascer no login (A04), antes do evento do GoTrue chegar.
  void definir(Session? sessao) => state = sessao;
}

final sessaoProvider = NotifierProvider<SessaoNotifier, Session?>(SessaoNotifier.new);

/// Faz o provider que chamou ser relido quando a conta muda (sair e entrar com outra no mesmo
/// aparelho). Todo provider com dados da pessoa que não seja `autoDispose` deve chamar (PGX-461).
String? observarUsuario(Ref ref) => ref.watch(sessaoProvider.select((s) => s?.user.id));

final autenticacaoRepositorioProvider = Provider<AutenticacaoRepositorio>((ref) {
  return AutenticacaoRepositorio(
    ref.watch(authProvider),
    antesDeSair: () async {
      await limparCacheAvisos();
      final endpoint = await ref.read(notificacaoNavegadorProvider).endpointAtual();
      if (endpoint != null && endpoint.isNotEmpty) {
        await ref.read(avisosRepositorioProvider).removerDispositivo(endpoint);
      }
    },
  );
});

/// Login em andamento entre A03 e A04.
class FluxoLogin {
  final String telefoneE164;
  final String? redirectTo;
  final bool reautenticar;

  /// Canal do primeiro envio (D-19): WhatsApp com a flag `otp_whatsapp` ligada, senão SMS.
  final OtpChannel canal;
  const FluxoLogin({
    required this.telefoneE164,
    this.redirectTo,
    this.reautenticar = false,
    this.canal = OtpChannel.sms,
  });
}

class FluxoLoginNotifier extends Notifier<FluxoLogin?> {
  @override
  FluxoLogin? build() => null;
  void iniciar(FluxoLogin fluxo) => state = fluxo;
  void limpar() => state = null;
}

final fluxoLoginProvider = NotifierProvider<FluxoLoginNotifier, FluxoLogin?>(FluxoLoginNotifier.new);

/// PGX-441: quantas reautenticações deram certo desde que o app abriu. Quem mandou a pessoa
/// reautenticar compara com o valor de antes para saber se pode seguir com o pedido.
class ReautenticacoesNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void registrar() => state++;
}

final reautenticacoesProvider = NotifierProvider<ReautenticacoesNotifier, int>(ReautenticacoesNotifier.new);
