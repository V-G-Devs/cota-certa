import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/tema.dart';

/// Código do convite: maiúsculas, sem espaços, 4 a 12 letras (A–Z) ou números; senão `null`.
String? normalizarCodigoConvite(String entrada) {
  final c = entrada.replaceAll(RegExp(r'\s'), '').toUpperCase();
  return RegExp(r'^[A-Z0-9]{4,12}$').hasMatch(c) ? c : null;
}

/// Modal "Entrar com código": leva ao convite `/b/<CODIGO>` (tela da F05).
Future<void> mostrarEntrarComCodigo(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: CoresCotaCerta.papel,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
  builder: (folha) => const _EntrarComCodigo(),
);

class _EntrarComCodigo extends StatefulWidget {
  const _EntrarComCodigo();
  @override
  State<_EntrarComCodigo> createState() => _EntrarComCodigoState();
}

class _EntrarComCodigoState extends State<_EntrarComCodigo> {
  final _campo = TextEditingController();

  @override
  void dispose() {
    _campo.dispose();
    super.dispose();
  }

  void _entrar() {
    final codigo = normalizarCodigoConvite(_campo.text);
    if (codigo == null) return;
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    router.go('/b/$codigo');
  }

  @override
  Widget build(BuildContext context) {
    final valido = normalizarCodigoConvite(_campo.text) != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 20, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text('Entrar com código', style: Theme.of(context).textTheme.titleLarge)),
          const SizedBox(height: 6),
          const Text(
            'Digite o código do convite que o organizador mandou.',
            style: TextStyle(color: CoresCotaCerta.textoSecundario),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('campo-codigo-convite'),
            controller: _campo,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [LengthLimitingTextInputFormatter(16)],
            decoration: InputDecoration(
              labelText: 'Código do convite',
              hintText: 'FIRMA26',
              filled: true,
              fillColor: CoresCotaCerta.nuvem,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _entrar(),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: valido ? _entrar : null, child: const Text('Entrar')),
        ],
      ),
    );
  }
}
