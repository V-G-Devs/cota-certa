// Service worker de Web Push do Cota Certa (F14.8, escopo '/').
// Mantido enxuto e focado em notificacoes push, sem interferir no carregamento do app Flutter.

self.addEventListener('install', function () {
  self.skipWaiting();
});

self.addEventListener('activate', function (event) {
  event.waitUntil(self.clients.claim());
});

function linkSeguro(valor) {
  if (typeof valor !== 'string') return '/avisos';
  if (!valor.startsWith('/') || valor.startsWith('//')) return '/avisos';
  return valor;
}

self.addEventListener('push', function (event) {
  let dados = {};
  if (event.data) {
    try {
      dados = event.data.json() || {};
    } catch (_) {
      dados = { corpo: event.data.text() };
    }
  }

  const titulo = typeof dados.titulo === 'string' && dados.titulo.length > 0
    ? dados.titulo
    : 'Cota Certa';
  const corpo = typeof dados.corpo === 'string' ? dados.corpo : '';
  const link = linkSeguro(dados.link);
  const tag = typeof dados.id === 'string' && dados.id.length > 0 ? dados.id : undefined;

  event.waitUntil(
    self.registration.showNotification(titulo, {
      body: corpo,
      data: { link: link },
      tag: tag,
      icon: '/icons/Icon-192.png',
    })
  );
});

self.addEventListener('notificationclick', function (event) {
  event.notification.close();
  const caminho = linkSeguro(event.notification.data && event.notification.data.link);
  const destino = new URL(caminho, self.location.origin).href;

  event.waitUntil(
    self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(function (janelas) {
      for (const janela of janelas) {
        if (janela.url.startsWith(self.location.origin)) {
          if ('navigate' in janela) {
            return janela.navigate(destino).then(function (atualizada) {
              return (atualizada || janela).focus();
            }).catch(function () {
              return janela.focus();
            });
          }
          return janela.focus();
        }
      }
      return self.clients.openWindow(destino);
    })
  );
});
