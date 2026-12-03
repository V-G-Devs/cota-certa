import 'package:material_ui/material_ui.dart';

import '../../../nucleo/tema.dart';
import '../dados/modelos_convite.dart';

/// Itens da versão vigente dos combinados (o que a pessoa aceita ao reservar).
Future<void> mostrarCombinados(BuildContext context, CombinadosConvite combinados) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: CoresCotaCerta.papel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (folha) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .7,
        builder: (context, rolagem) => ListView(
          controller: rolagem,
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          children: [
            Semantics(
              header: true,
              child: Text('Combinados do bolão', style: Theme.of(context).textTheme.titleLarge),
            ),
            const SizedBox(height: 4),
            Text('Versão ${combinados.versao}', style: const TextStyle(color: CoresCotaCerta.textoSecundario)),
            const SizedBox(height: 12),
            for (final (i, item) in combinados.itens.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 24, child: Text('${i + 1}.', style: const TextStyle(fontWeight: FontWeight.w700))),
                    Expanded(child: Text(item)),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            FilledButton(onPressed: () => Navigator.of(folha).pop(), child: const Text('Fechar')),
          ],
        ),
      ),
    );
