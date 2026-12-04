import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/tema.dart';
import '../estado/avisos_providers.dart';
import '../navegador/notificacao_navegador.dart';

class _EstadoAtivacao {
  final String permissao;
  final bool enviando;
  final String? erro;

  const _EstadoAtivacao({
    required this.permissao,
    this.enviando = false,
    this.erro,
  });

  _EstadoAtivacao copyWith({String? permissao, bool? enviando, String? erro, bool limparErro = false}) =>
      _EstadoAtivacao(
        permissao: permissao ?? this.permissao,
        enviando: enviando ?? this.enviando,
        erro: limparErro ? null : (erro ?? this.erro),
      );
}

class _AtivacaoNotificacoesNotifier extends AsyncNotifier<_EstadoAtivacao> {
  @override
  Future<_EstadoAtivacao> build() async {
    final nav = ref.watch(notificacaoNavegadorProvider);
    if (!nav.suportado || (nav.ehIos && !nav.naTelaInicial)) {
      return const _EstadoAtivacao(permissao: 'default');
    }
    final p = await nav.permissao();
    return _EstadoAtivacao(permissao: p);
  }

  Future<void> ativar() async {
    final nav = ref.read(notificacaoNavegadorProvider);
    if (!nav.suportado || (nav.ehIos && !nav.naTelaInicial)) return;

    final atual = state.value ?? const _EstadoAtivacao(permissao: 'default');
    if (atual.enviando) return;
    state = AsyncData(atual.copyWith(enviando: true, limparErro: true));

    try {
      final vapid = ref.read(vapidChavePublicaProvider);
      final assinatura = await nav.pedirEAssinar(vapid);
      if (assinatura != null) {
        await ref.read(avisosRepositorioProvider).registrarDispositivo(assinatura);
        state = const AsyncData(_EstadoAtivacao(permissao: 'granted'));
        return;
      }
      final novaPermissao = await nav.permissao();
      state = AsyncData(_EstadoAtivacao(permissao: novaPermissao));
    } on ErroApp catch (e) {
      final novaPermissao = await nav.permissao();
      state = AsyncData(_EstadoAtivacao(permissao: novaPermissao, erro: e.mensagem));
    } catch (_) {
      final novaPermissao = await nav.permissao();
      state = AsyncData(
        _EstadoAtivacao(permissao: novaPermissao, erro: mensagemDoCodigo('erro_inesperado')),
      );
    }
  }
}

final _ativacaoNotificacoesProvider = AsyncNotifierProvider<_AtivacaoNotificacoesNotifier, _EstadoAtivacao>(
  _AtivacaoNotificacoesNotifier.new,
  retry: (_, _) => null,
);

/// Cartão de ativação de notificações Web Push (F14.8).
class AtivarNotificacoes extends ConsumerWidget {
  const AtivarNotificacoes({
    super.key,
    this.ocultarSeAtivado = false,
    this.aoAbrirTelaInicial,
  });

  /// Usado no topo da tela Avisos para esconder quando o navegador já tem permissão.
  final bool ocultarSeAtivado;

  /// Callback opcional para abrir o convite "adicionar à tela inicial" (F14.9) no iPhone.
  final VoidCallback? aoAbrirTelaInicial;

  void _mostrarPassoIphone(BuildContext context) {
    if (aoAbrirTelaInicial != null) {
      aoAbrirTelaInicial!();
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: CoresCotaCerta.papel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => const Padding(
        padding: EdgeInsets.fromLTRB(24, 24, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Adicionar à tela inicial', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
            SizedBox(height: 10),
            Text('No Safari, toque em Compartilhar e depois em Adicionar à Tela de Início.'),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nav = ref.watch(notificacaoNavegadorProvider);
    if (!nav.suportado) {
      return const SizedBox.shrink();
    }
    if (nav.ehIos && !nav.naTelaInicial) {
      return Card(
        color: CoresCotaCerta.papel,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('No iPhone, as notificações só funcionam com o site na tela inicial.'),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => _mostrarPassoIphone(context),
                  child: const Text('Ver como adicionar'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final estadoAsync = ref.watch(_ativacaoNotificacoesProvider);
    final estado = estadoAsync.value;
    if (estado == null) {
      return const SizedBox.shrink();
    }

    if (estado.permissao == 'granted') {
      if (ocultarSeAtivado) return const SizedBox.shrink();
      return Card(
        color: CoresCotaCerta.papel,
        child: const Padding(
          padding: EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(Icons.notifications_active_outlined, color: CoresCotaCerta.esmeralda, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text('Notificações ativadas', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
      );
    }

    if (estado.permissao == 'denied') {
      return Card(
        color: CoresCotaCerta.papel,
        child: const Padding(
          padding: EdgeInsets.all(14),
          child: Text('Notificações bloqueadas neste navegador. Você continua vendo tudo em Avisos.'),
        ),
      );
    }

    return Card(
      color: CoresCotaCerta.papel,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Receba avisos importantes do bolão direto no navegador.',
              style: TextStyle(color: CoresCotaCerta.textoSecundario),
            ),
            if (estado.erro != null) ...[
              const SizedBox(height: 8),
              FaixaAviso(estado.erro!, tipo: TipoFaixa.erro),
            ],
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: estado.enviando
                  ? null
                  : () => ref.read(_ativacaoNotificacoesProvider.notifier).ativar(),
              icon: const Icon(Icons.notifications_outlined, size: 18),
              label: const Text('Ativar notificações'),
            ),
          ],
        ),
      ),
    );
  }
}
