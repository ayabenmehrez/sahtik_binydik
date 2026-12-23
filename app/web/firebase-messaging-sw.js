// Notifications push du Web. Ce fichier est chargé par Firebase sous ce nom exact.
// Il lit le message lui-même : aucune configuration ni bibliothèque à charger ici.

const SOURCE = 'push-sa7tik';
const onglets = () => self.clients.matchAll({ type: 'window', includeUncontrolled: true });

self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (e) => e.waitUntil(self.clients.claim()));

self.addEventListener('push', (e) => {
  let m = {};
  try { m = e.data ? e.data.json() : {}; } catch (_) { /* message illisible : texte général */ }
  e.waitUntil((async () => {
    // Application visible : elle affiche déjà la nouveauté
    if ((await onglets()).some((c) => c.visibilityState === 'visible')) return;
    const n = m.notification || {};
    const d = m.data || {};
    await self.registration.showNotification(n.title || 'Sa7tik bin ydik', {
      body: n.body || 'Vous avez une nouvelle notification.',
      icon: '/icons/Icon-192.png',
      tag: d.notification_id,
      data: { type: d.type, notification_id: d.notification_id },
    });
  })());
});

self.addEventListener('notificationclick', (e) => {
  e.notification.close();
  const d = e.notification.data || {};
  e.waitUntil((async () => {
    const [onglet] = await onglets();
    if (onglet) {
      onglet.postMessage({ source: SOURCE, type: d.type, notification_id: d.notification_id });
      return onglet.focus();
    }
    const adresse = new URL('/', self.location.origin);
    if (d.type) adresse.searchParams.set('push', d.type);
    if (d.notification_id) adresse.searchParams.set('n', d.notification_id);
    return self.clients.openWindow(adresse.href);
  })());
});
