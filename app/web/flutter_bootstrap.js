// Bootstrap customizado do Flutter Web (Flutter 3.50): carrega o app sem registrar o
// flutter_service_worker.js padrao no escopo '/', evitando disputa com o push_sw.js (F14.8).
{{flutter_js}}
{{flutter_build_config}}
_flutter.loader.load();
