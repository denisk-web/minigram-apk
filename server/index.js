const WebSocket = require('ws');

const wss = new WebSocket.Server({ port: process.env.PORT || 8080 });

wss.on('connection', (ws) => {
  ws.room = null;

  ws.on('message', (raw) => {
    let payload;
    try {
      payload = JSON.parse(raw.toString());
    } catch (_) {
      return;
    }

    if (payload.type === 'join' && typeof payload.room === 'string') {
      ws.room = payload.room;
      return;
    }

    if (payload.type === 'message') {
      const targetRoom = payload.room || ws.room;
      if (!targetRoom) return;

      const outgoing = JSON.stringify({
        type: 'message',
        room: targetRoom,
        sender: payload.sender || 'Аноним',
        text: payload.text || '',
        time: payload.time || '',
      });

      wss.clients.forEach((client) => {
        if (
          client.readyState === WebSocket.OPEN &&
          client.room === targetRoom
        ) {
          client.send(outgoing);
        }
      });
    }
  });
});

console.log('WebSocket сервер с поддержкой комнат запущен');
