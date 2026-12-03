import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../../../nucleo/whatsapp.dart';
import '../estado/pagamentos_providers.dart';

/// Tela D06 — Alerta de troca da chave Pix (`/bolao/:id/alerta-chave`).
/// Sem pausa de 24 h (D-13.27); sempre exibe o aviso do nome do recebedor (D-13.28).
class TelaAlertaChave extends ConsumerStatefulWidget {
  const TelaAlertaChave({
    super.key,
    required this.bolaoId,
    this.versaoId,
    this.mascaraAnterior = '',
    this.mascaraNova = '',
    this.nomeRecebedor = '',
    this.alteradaEm,
    this.nomeOrganizador = 'organizador',
    this.nomeBolao = 'bolão',
    this.telefoneOrganizador,
    this.reservaId,
  });

  final String bolaoId;
  final String? versaoId;
  final String mascaraAnterior;
  final String mascaraNova;
  final String nomeRecebedor;
  final DateTime? alteradaEm;
  final String nomeOrganizador;
  final String nomeBolao;
  final String? telefoneOrganizador;
  final String? reservaId;

  @override
  ConsumerState<TelaAlertaChave> createState() => _TelaAlertaChaveState();
}

class _TelaAlertaChaveState extends ConsumerState<TelaAlertaChave> {
  static const _avisoRecebedor = 'Confira no seu banco se o nome do recebedor é este antes de confirmar';

  bool _enviando = false;
  String? _erro;

  Future<void> _confirmarNoWhatsApp() async {
    final texto =
        'Oi ${widget.nomeOrganizador}, recebi no Cota Certa o aviso de que a chave Pix do ${widget.nomeBolao} mudou para ${widget.mascaraNova}. Foi você mesmo quem trocou?';
    final uri = linkWhatsApp(texto, telefone: widget.telefoneOrganizador);
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        setState(() => _erro = 'Não foi possível abrir o WhatsApp.');
      }
    }
  }

  Future<void> _estaTudoCerto() async {
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      if (widget.versaoId != null && widget.versaoId!.isNotEmpty) {
        await ref.read(pagamentosRepositorioProvider).confirmarAvisoPix(widget.bolaoId, widget.versaoId!);
      }
      if (!mounted) return;
      if (widget.reservaId != null && widget.reservaId!.isNotEmpty) {
        ref.invalidate(pixCotaProvider(widget.reservaId!));
        context.go('/bolao/${widget.bolaoId}/pix/${widget.reservaId}');
      } else if (context.canPop()) {
        context.pop();
      } else {
        context.go('/inicio');
      }
    } on ErroApp catch (e) {
      if (!mounted) return;
      setState(() => _erro = e.mensagem);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Alerta de segurança')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('A chave Pix mudou', style: Theme.of(context).textTheme.headlineSmall),
              if (widget.alteradaEm != null) ...[
                const SizedBox(height: 6),
                Text(
                  'Troca registrada em ${formatarDataHora(widget.alteradaEm!)}',
                  style: const TextStyle(color: CoresCotaCerta.textoSecundario),
                ),
              ],
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Antes: ${widget.mascaraAnterior}'),
                      const SizedBox(height: 8),
                      Text(
                        'Agora: ${widget.mascaraNova}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      if (widget.nomeRecebedor.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text('Recebedor: ${widget.nomeRecebedor}', style: Theme.of(context).textTheme.titleSmall),
                      ],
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
                onPressed: _confirmarNoWhatsApp,
                child: const Text('Confirmar com o organizador no WhatsApp'),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _enviando ? null : _estaTudoCerto,
                child: Text(_enviando ? 'Confirmando...' : 'Está tudo certo'),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => context.push('/bolao/${widget.bolaoId}/denuncia'),
                child: const Text('Algo estranho? Denunciar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
