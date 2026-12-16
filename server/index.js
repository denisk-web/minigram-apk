const WebSocket = require('ws');

const wss = new WebSocket.Server({ port: process.env.PORT || 8080 });
const clients = new Set();

wss.on('connection', (ws) => {
  clients.add(ws);

  ws.on('message', (raw) => {
    // Ожидаем JSON: { "sender": "Алекс", "text": "Привет!", "time": "14:20" }
    const messageStr = raw.toString();
    for (const client of clients) {
      if (client.readyState === WebSocket.OPEN) {
        client.send(messageStr);
      }
    }
  });

  ws.on('close', () => clients.delete(ws));
});

console.log('WebSocket сервер запущен на порту 8080');
