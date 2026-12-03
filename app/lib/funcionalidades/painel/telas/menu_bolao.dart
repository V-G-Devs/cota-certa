import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../dados/painel_repositorio.dart';

/// Item do menu de gestão do bolão. As fases seguintes acrescentam itens (F05: pedidos, cadastro
/// manual, co-organizador, aprovação, novo código).
class ItemMenuBolao {
  final String rotulo;
  final String rota;
  final bool visivel;
  const ItemMenuBolao({required this.rotulo, required this.rota, required this.visivel});
}

/// Menu "⋮" do painel. Sem item visível, não aparece.
class MenuBolao extends StatelessWidget {
  const MenuBolao({super.key, required this.painel, required this.itens});
  final PainelBolao painel;
  final List<ItemMenuBolao> itens;

  @override
  Widget build(BuildContext context) {
    final visiveis = itens.where((i) => i.visivel).toList();
    if (visiveis.isEmpty) return const SizedBox.shrink();
    return PopupMenuButton<String>(
      key: const Key('menu-bolao'),
      tooltip: 'Gerenciar bolão',
      icon: const Icon(Icons.more_vert),
      onSelected: (rota) => context.go(rota),
      itemBuilder: (_) => [for (final i in visiveis) PopupMenuItem(value: i.rota, child: Text(i.rotulo))],
    );
  }
}

/// Itens da F04 (só o organizador gerencia; o co-organizador vê o painel sem ações, D-13.7).
List<ItemMenuBolao> itensMenuF04(PainelBolao p) => [
  ItemMenuBolao(rotulo: 'Convite e QR', rota: '/bolao/${p.id}/publicado', visivel: p.organizador),
];
