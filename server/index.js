const WebSocket = require('ws');

const wss = new WebSocket.Server({ port: process.env.PORT || 8080 });

// Хранилище истории по комнатам: { [roomId]: [msg, ...] }
const historyByRoom = {
  favorites: [],
  general: [],
  random: [],
};

const MAX_HISTORY = 50;

function getRoomHistory(roomId) {
  if (!historyByRoom[roomId]) {
    historyByRoom[roomId] = [];
  }
  return historyByRoom[roomId];
}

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
      const roomId = payload.room.trim();
      if (!roomId) return;

      ws.room = roomId;
      const history = getRoomHistory(roomId);

      // Отправляем историю только вошедшему клиенту
      ws.send(
        JSON.stringify({
          type: 'history',
          room: roomId,
          messages: history,
        })
      );
      return;
    }

    if (payload.type === 'typing') {
      const targetRoom = payload.room || ws.room;
      if (!targetRoom) return;

      const typingPacket = JSON.stringify({
        type: 'typing',
        room: targetRoom,
        sender: payload.sender || 'Кто-то',
      });

      wss.clients.forEach((client) => {
        if (
          client !== ws &&
          client.readyState === WebSocket.OPEN &&
          client.room === targetRoom
        ) {
          client.send(typingPacket);
        }
      });
      return;
    }

    if (payload.type === 'message') {
      const targetRoom = (payload.room || ws.room || '').trim();
      if (!targetRoom) return;

      const outgoingMessage = {
        type: 'message',
        room: targetRoom,
        sender: payload.sender || 'Аноним',
        text: payload.text || '',
        time: payload.time || '',
      };

      const history = getRoomHistory(targetRoom);
      history.push(outgoingMessage);
      if (history.length > MAX_HISTORY) {
        history.shift();
      }

      const serialized = JSON.stringify(outgoingMessage);

      wss.clients.forEach((client) => {
        if (
          client.readyState === WebSocket.OPEN &&
          client.room === targetRoom
        ) {
          client.send(serialized);
        }
      });
    }
  });
});

console.log('WebSocket сервер с комнатами, историей и статусом печати запущен');
