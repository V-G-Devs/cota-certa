import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../nucleo/erros.dart';
import '../../../nucleo/tema.dart';
import '../../../nucleo/whatsapp.dart';
import '../estado/pagamentos_providers.dart';

/// Tela D05 — Cobrar no grupo (`/bolao/:id/cobrar`).
/// Busca as duas versões (sem pagos e com pagos) na abertura para alternar mesmo sem conexão.
class TelaCobrarGrupo extends ConsumerStatefulWidget {
  const TelaCobrarGrupo({super.key, required this.bolaoId});

  final String bolaoId;

  @override
  ConsumerState<TelaCobrarGrupo> createState() => _TelaCobrarGrupoState();
}

class _TelaCobrarGrupoState extends ConsumerState<TelaCobrarGrupo> {
  final _controlador = TextEditingController();
  bool _carregando = true;
  bool _incluirPagos = false;
  bool _copiado = false;
  String? _erro;
  String? _textoSemPagos;
  String? _textoComPagos;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _controlador.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final repo = ref.read(pagamentosRepositorioProvider);
      final resultados = await Future.wait([
        repo.gerarTextoLembrete(widget.bolaoId, incluirPagos: false),
        repo.gerarTextoLembrete(widget.bolaoId, incluirPagos: true),
      ]);
      if (!mounted) return;
      setState(() {
        _textoSemPagos = resultados[0];
        _textoComPagos = resultados[1];
        _controlador.text = _incluirPagos ? _textoComPagos! : _textoSemPagos!;
        _carregando = false;
      });
    } on ErroApp catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = e.mensagem;
        _carregando = false;
      });
    }
  }

  void _alternarPagos(bool valor) {
    setState(() {
      _incluirPagos = valor;
      _copiado = false;
      final texto = valor ? _textoComPagos : _textoSemPagos;
      if (texto != null) {
        _controlador.text = texto;
      }
    });
  }

  Future<void> _copiar() async {
    await Clipboard.setData(ClipboardData(text: _controlador.text));
    if (!mounted) return;
    setState(() => _copiado = true);
  }

  Future<void> _enviarWhatsApp() async {
    final uri = linkWhatsApp(_controlador.text);
    try {
      final abriu = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!abriu && mounted) {
        setState(() => _erro = 'Não foi possível abrir o WhatsApp. Use "Copiar texto".');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _erro = 'Não foi possível abrir o WhatsApp. Use "Copiar texto".');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cobrar no grupo')),
      body: SafeArea(
        child: _carregando
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_erro != null && _textoSemPagos == null) ...[
                      Text(_erro!, style: const TextStyle(color: CoresCotaCerta.vermelho)),
                      const SizedBox(height: 12),
                      FilledButton(onPressed: _carregar, child: const Text('Tentar de novo')),
                    ] else ...[
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Incluir lista de quem já pagou'),
                        subtitle: const Text('Por padrão ninguém é exposto'),
                        value: _incluirPagos,
                        onChanged: _alternarPagos,
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _controlador,
                        maxLines: 5,
                        decoration: const InputDecoration(
                          labelText: 'Mensagem para o grupo',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      if (_erro != null) ...[
                        const SizedBox(height: 8),
                        Text(_erro!, style: const TextStyle(color: CoresCotaCerta.vermelho)),
                      ],
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _enviarWhatsApp,
                        child: const Text('Enviar no WhatsApp'),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: _copiar,
                        child: Text(_copiado ? 'Texto copiado' : 'Copiar texto'),
                      ),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}
