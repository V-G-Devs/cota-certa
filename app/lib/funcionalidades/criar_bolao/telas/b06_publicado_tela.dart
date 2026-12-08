import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../../conta/estado/minha_conta.dart';
import '../../convite/textos_convite.dart';
import '../dados/modelos.dart';
import 'estrutura_passo.dart';

/// B06: bolão publicado, prévia do convite, código, WhatsApp e QR.
class B06PublicadoTela extends ConsumerWidget {
  const B06PublicadoTela({super.key, required this.bolaoId});
  final String bolaoId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ComRascunho(
        bolaoId: bolaoId,
        saidaSemDados: ('Ir para o painel', '/bolao/$bolaoId'),
        construir: (r) => _tela(context, ref, r),
      );

  Widget _tela(BuildContext context, WidgetRef ref, RascunhoBolao r) {
    final codigo = r.codigo ?? '';
    final link = linkConvite(codigo);
    final conta = ref.watch(minhaContaProvider).value;
    final organizador = (conta?.nomeCurto ?? conta?.nome ?? '').trim();
    final texto = textoConvite(
      nomeBolao: r.nome,
      cotaCt: r.cotaCt,
      totalCotas: r.totalCotas,
      maxPorPessoa: r.maxPorPessoa,
      fechaEm: r.fechaEm,
      link: link,
      organizador: organizador.isEmpty ? 'o organizador' : organizador,
    );

    Future<void> copiar(String valor) async {
      await Clipboard.setData(ClipboardData(text: valor));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copiado')));
      }
    }

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.check_circle, size: 56, color: CoresCotaCerta.esmeralda),
              const SizedBox(height: 12),
              Semantics(
                header: true,
                child: const Text(
                  'Bolão publicado!',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontFamily: 'ClashDisplay', fontWeight: FontWeight.w600, fontSize: 30),
                ),
              ),
              const Text('Agora é só chamar a galera.', textAlign: TextAlign.center),
              const SizedBox(height: 20),
              const Text('Como aparece no WhatsApp', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCF8C6),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.nome, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(
                      '${formatarCentavos(r.cotaCt)} por cota · fecha ${formatarDataHora(r.fechaEm).split(' ').first}',
                    ),
                    Text('0 de ${r.totalCotas} cotas'),
                    const SizedBox(height: 6),
                    Text(link, style: const TextStyle(color: CoresCotaCerta.azul)),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text('Código do bolão', style: TextStyle(color: CoresCotaCerta.textoSecundario)),
              Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      codigo,
                      style: const TextStyle(fontFamily: 'ClashDisplay', fontSize: 28, letterSpacing: 2),
                    ),
                  ),
                  TextButton.icon(
                    key: const Key('b06-copiar-codigo'),
                    onPressed: () => copiar(codigo),
                    icon: const Icon(Icons.copy, size: 18),
                    label: const Text('Copiar'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('b06-whatsapp'),
                onPressed: () => compartilharNoWhatsApp(texto),
                icon: const Icon(Icons.send, size: 18),
                label: const Text('Enviar no WhatsApp'),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('b06-copiar-link'),
                onPressed: () => copiar(link),
                icon: const Icon(Icons.link, size: 18),
                label: const Text('Copiar link'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('b06-qr'),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => AlertDialog(
                    title: Text(r.nome),
                    content: SizedBox(
                      width: 260,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Semantics(
                            label: 'QR Code do convite',
                            image: true,
                            child: QrImageView(data: link, size: 240),
                          ),
                          Text(codigo, style: const TextStyle(fontSize: 22, letterSpacing: 2)),
                        ],
                      ),
                    ),
                    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fechar'))],
                  ),
                ),
                icon: const Icon(Icons.qr_code_2, size: 18),
                label: const Text('Mostrar QR para imprimir'),
              ),
              const SizedBox(height: 16),
              const Text(
                'Só convide quem você conhece. O app só organiza; o pagamento é direto com você.',
                style: TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario),
              ),
              const SizedBox(height: 16),
              TextButton(
                key: const Key('b06-painel'),
                onPressed: () => context.go('/bolao/$bolaoId'),
                child: const Text('Ir para o painel'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
