import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../nucleo/relogio.dart';
import '../../../nucleo/tema.dart';
import '../navegador/instalacao_web.dart';
import 'ativar_notificacoes.dart';

const chaveConviteTelaInicialDispensadoEm = 'convite_tela_inicial_dispensado_em';
const _duracaoDispensa = Duration(days: 7);

/// Verdadeiro enquanto ainda não se passaram 7 dias desde [dispensadoEm].
bool estaDispensadoConviteTelaInicial(DateTime? dispensadoEm, DateTime agora) {
  if (dispensadoEm == null) return false;
  return agora.toUtc().difference(dispensadoEm.toUtc()) < _duracaoDispensa;
}

class _ConviteTelaInicialNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    final agora = ref.watch(agoraProvider)();
    try {
      final prefs = await SharedPreferences.getInstance();
      final bruto = prefs.getString(chaveConviteTelaInicialDispensadoEm);
      final data = bruto == null ? null : DateTime.tryParse(bruto)?.toUtc();
      return estaDispensadoConviteTelaInicial(data, agora);
    } catch (_) {
      return false;
    }
  }

  Future<void> dispensar() async {
    state = const AsyncData(true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final agora = ref.read(agoraProvider)().toUtc();
      await prefs.setString(chaveConviteTelaInicialDispensadoEm, agora.toIso8601String());
    } catch (_) {
      // Melhor esforço: já escondeu na sessão atual.
    }
  }

  void ocultarNestaSessao() {
    state = const AsyncData(true);
  }
}

final _conviteDispensadoProvider = AsyncNotifierProvider<_ConviteTelaInicialNotifier, bool>(
  _ConviteTelaInicialNotifier.new,
  retry: (_, _) => null,
);

/// Convite para adicionar o site à tela inicial (D-13.6, F14.9).
/// Quando o site já está na tela inicial, mostra apenas [AtivarNotificacoes].
class ConviteTelaInicial extends ConsumerWidget {
  const ConviteTelaInicial({super.key, this.ignorarDispensa = false});

  /// Usado ao abrir o passo a passo manualmente pelo atalho de notificações no iPhone.
  final bool ignorarDispensa;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final instalacao = ref.watch(instalacaoWebProvider);

    if (instalacao.naTelaInicial) {
      return const AtivarNotificacoes();
    }

    if (!instalacao.podePedir && !instalacao.ehIos) {
      return const SizedBox.shrink();
    }

    if (!ignorarDispensa) {
      final dispensado = ref.watch(_conviteDispensadoProvider).value ?? false;
      if (dispensado) return const SizedBox.shrink();
    }

    return Card(
      color: CoresCotaCerta.papel,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (instalacao.podePedir) ...[
              const Text(
                'Adicione o Cota Certa à tela inicial para receber os avisos do bolão.',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () async {
                  final aceitou = await instalacao.pedir();
                  if (aceitou) {
                    ref.read(_conviteDispensadoProvider.notifier).ocultarNestaSessao();
                  }
                },
                icon: const Icon(Icons.add_to_home_screen, size: 18),
                label: const Text('Adicionar à tela inicial'),
              ),
            ] else if (instalacao.ehIos) ...[
              const Text(
                'No Safari, toque em Compartilhar e depois em Adicionar à Tela de Início.',
              ),
            ],
            if (!ignorarDispensa)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => ref.read(_conviteDispensadoProvider.notifier).dispensar(),
                  child: const Text('Agora não'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
