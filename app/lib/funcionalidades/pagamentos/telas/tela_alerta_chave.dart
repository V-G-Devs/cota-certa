import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../../../nucleo/whatsapp.dart';
import '../dados/modelos.dart';
import '../estado/pagamentos_providers.dart';

/// Tela D06 — Alerta de troca da chave Pix (`/bolao/:id/alerta-chave?reservaId=...`).
/// Sem pausa de 24 h (D-13.27); sempre exibe o aviso do nome do recebedor (D-13.28).
/// Chave, recebedor e data vêm do servidor pela reserva (Edge `gerar_pix_cota`), nunca do link:
/// um link montado por terceiros não consegue mostrar uma chave falsa como se fosse o alerta oficial.
class TelaAlertaChave extends ConsumerStatefulWidget {
  const TelaAlertaChave({super.key, required this.bolaoId, this.reservaId});

  final String bolaoId;
  final String? reservaId;

  @override
  ConsumerState<TelaAlertaChave> createState() => _TelaAlertaChaveState();
}

class _TelaAlertaChaveState extends ConsumerState<TelaAlertaChave> {
  static const _avisoRecebedor = 'Confira no seu banco se o nome do recebedor é este antes de confirmar';

  bool _enviando = false;
  String? _erro;

  Future<void> _confirmarNoWhatsApp(AvisoChavePendente aviso) async {
    final texto =
        'Oi, recebi no Cota Certa o aviso de que a chave Pix do bolão mudou para '
        '${aviso.mascaraNova}. Foi você mesmo quem trocou?';
    try {
      await launchUrl(linkWhatsApp(texto), mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        setState(() => _erro = 'Não foi possível abrir o WhatsApp.');
      }
    }
  }

  Future<void> _estaTudoCerto(AvisoChavePendente aviso) async {
    final reservaId = widget.reservaId!;
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      await ref.read(pagamentosRepositorioProvider).confirmarAvisoPix(widget.bolaoId, aviso.versaoId);
      if (!mounted) return;
      ref.invalidate(pixCotaProvider(reservaId));
      context.go('/bolao/${widget.bolaoId}/pix/$reservaId');
    } on ErroApp catch (e) {
      if (!mounted) return;
      setState(() => _erro = e.mensagem);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reservaId = widget.reservaId;
    return Scaffold(
      appBar: AppBar(title: const Text('Alerta de segurança')),
      body: SafeArea(
        child: reservaId == null || reservaId.isEmpty
            ? _semAlerta('Abra o alerta pela sua reserva, no bolão.')
            : ref
                  .watch(pixCotaProvider(reservaId))
                  .when(
                    loading: () => const Center(child: CircularProgressIndicator()),
                    error: (e, _) => _semAlerta(e is ErroApp ? e.mensagem : mensagemDoCodigo('erro_inesperado')),
                    data: (pix) => pix.avisoChave == null
                        ? _semAlerta('Não há troca de chave pendente para a sua reserva.')
                        : _alerta(pix, pix.avisoChave!),
                  ),
      ),
    );
  }

  Widget _semAlerta(String texto) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(texto, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton(onPressed: () => context.go('/inicio'), child: const Text('Voltar ao início')),
        ],
      ),
    );
  }

  Widget _alerta(PixCota pix, AvisoChavePendente aviso) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('A chave Pix mudou', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text(
            'Troca registrada em ${formatarDataHora(aviso.alteradaEm)}',
            style: const TextStyle(color: CoresCotaCerta.textoSecundario),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Antes: ${aviso.mascaraAnterior}'),
                  const SizedBox(height: 8),
                  Text('Agora: ${aviso.mascaraNova}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                  Text('Recebedor: ${pix.nomeRecebedor}', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 8),
                  const Text(_avisoRecebedor),
                ],
              ),
            ),
          ),
          if (_erro != null) ...[
            const SizedBox(height: 12),
            Text(_erro!, style: const TextStyle(color: CoresCotaCerta.vermelho)),
          ],
          const SizedBox(height: 20),
          OutlinedButton(
            onPressed: () => _confirmarNoWhatsApp(aviso),
            child: const Text('Confirmar com o organizador no WhatsApp'),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _enviando ? null : () => _estaTudoCerto(aviso),
            child: Text(_enviando ? 'Confirmando...' : 'Está tudo certo'),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => context.push('/bolao/${widget.bolaoId}/denuncia?tipo=denuncia_troca_pix'),
            child: const Text('Algo estranho? Denunciar'),
          ),
        ],
      ),
    );
  }
}
