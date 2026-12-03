import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _chave = 'onboarding_visto';

/// Se a pessoa já viu (ou pulou) a apresentação A02 neste aparelho.
class OnboardingVisto extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async => (await SharedPreferences.getInstance()).getBool(_chave) ?? false;

  /// Grava "visto". Falha do armazenamento não impede seguir para o login.
  Future<void> marcarVisto() async {
    state = const AsyncData(true);
    try {
      await (await SharedPreferences.getInstance()).setBool(_chave, true);
    } catch (_) {
      // sem armazenamento: a apresentação volta na próxima abertura, sem prejuízo
    }
  }
}

final onboardingVistoProvider = AsyncNotifierProvider<OnboardingVisto, bool>(OnboardingVisto.new);

/// Para onde a A01 manda depois da animação.
String destinoInicial({required bool logado, required bool onboardingVisto}) {
  if (logado) return '/inicio';
  return onboardingVisto ? '/entrar' : '/onboarding';
}
