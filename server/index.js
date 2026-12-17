const fs = require('fs');
const path = require('path');
const http = require('http');
const WebSocket = require('ws');

const PORT = process.env.PORT || 8080;
const DATA_DIR = path.join(__dirname, 'data');
const STORE_FILE = path.join(DATA_DIR, 'store.json');
const MAX_HISTORY = 100;

if (!fs.existsSync(DATA_DIR)) {
  fs.mkdirSync(DATA_DIR, { recursive: true });
}

let store = {
  rooms: [
    { id: 'favorites', name: 'Избранное' },
    { id: 'general', name: 'Общий чат' },
    { id: 'random', name: 'Флудилка' },
  ],
  messagesByRoom: {
    favorites: [],
    general: [],
    random: [],
  },
  users: {},
};

if (fs.existsSync(STORE_FILE)) {
  try {
    const raw = fs.readFileSync(STORE_FILE, 'utf8');
    const parsed = JSON.parse(raw);
    if (parsed && typeof parsed === 'object') {
      store = {
        rooms: Array.isArray(parsed.rooms) ? parsed.rooms : store.rooms,
        messagesByRoom:
          parsed.messagesByRoom && typeof parsed.messagesByRoom === 'object'
            ? parsed.messagesByRoom
            : store.messagesByRoom,
        users:
          parsed.users && typeof parsed.users === 'object'
            ? parsed.users
            : {},
      };
    }
  } catch (_) {}
}

function saveStore() {
  try {
    fs.writeFileSync(STORE_FILE, JSON.stringify(store, null, 2), 'utf8');
  } catch (_) {}
}

function normalizePhone(rawPhone) {
  return String(rawPhone || '').replace(/[^\d+]/g, '');
}

const otpCodes = new Map();

function readJsonBody(req) {
  return new Promise((resolve, reject) => {
    let body = '';
    req.on('data', (chunk) => {
      body += chunk.toString();
      if (body.length > 100000) reject(new Error('Too large'));
    });
    req.on('end', () => {
      try {
        resolve(body ? JSON.parse(body) : {});
      } catch (e) {
        reject(e);
      }
    });
    req.on('error', reject);
  });
}

function sendJson(res, statusCode, data) {
  res.writeHead(statusCode, {
    'Content-Type': 'application/json; charset=utf-8',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type',
  });
  res.end(JSON.stringify(data));
}

const server = http.createServer(async (req, res) => {
  if (req.method === 'OPTIONS') {
    return sendJson(res, 200, { ok: true });
  }

  if (req.method === 'POST' && req.url === '/auth/request-code') {
    try {
      const body = await readJsonBody(req);
      const phone = normalizePhone(body.phone);
      const nickname = typeof body.nickname === 'string' ? body.nickname.trim() : '';

      if (phone.length < 7) {
        return sendJson(res, 400, { ok: false, error: 'Введите корректный номер телефона' });
      }

      const code = String(Math.floor(100000 + Math.random() * 900000));
      otpCodes.set(phone, {
        code,
        nickname,
        expiresAt: Date.now() + 5 * 60 * 1000,
      });

      console.log(`[SMS OTP] Телефон: ${phone} | Код: ${code}`);
      return sendJson(res, 200, {
        ok: true,
        phone,
        expiresInSec: 300,
        devCode: code,
      });
    } catch (_) {
      return sendJson(res, 400, { ok: false, error: 'Ошибка запроса кода' });
    }
  }

  if (req.method === 'POST' && req.url === '/auth/verify-code') {
    try {
      const body = await readJsonBody(req);
      const phone = normalizePhone(body.phone);
      const code = String(body.code || '').trim();
      const requestedNick = typeof body.nickname === 'string' ? body.nickname.trim() : '';

      const entry = otpCodes.get(phone);
      if (!entry || Date.now() > entry.expiresAt) {
        return sendJson(res, 400, { ok: false, error: 'Код истёк или не запрашивался' });
      }
      if (entry.code !== code) {
        return sendJson(res, 400, { ok: false, error: 'Неверный код подтверждения' });
      }

      otpCodes.delete(phone);

      const existingUser = store.users[phone] || {};
      const finalNickname =
        requestedNick || entry.nickname || existingUser.nickname || `User_${phone.slice(-4)}`;

      store.users[phone] = {
        phone,
        nickname: finalNickname,
        verifiedAt: new Date().toISOString(),
      };
      saveStore();

      return sendJson(res, 200, {
        ok: true,
        phone,
        nickname: finalNickname,
      });
    } catch (_) {
      return sendJson(res, 400, { ok: false, error: 'Ошибка проверки кода' });
    }
  }

  res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
  res.end('Telegram WebSocket Server');
});

function getRoomMessages(roomId) {
  if (!Array.isArray(store.messagesByRoom[roomId])) {
    store.messagesByRoom[roomId] = [];
  }
  return store.messagesByRoom[roomId];
}

function broadcastToRoom(roomId, payloadObj, excludeWs = null) {
  const str = JSON.stringify(payloadObj);
  wss.clients.forEach((client) => {
    if (
      client !== excludeWs &&
      client.readyState === WebSocket.OPEN &&
      client.room === roomId
    ) {
      client.send(str);
    }
  });
}

function broadcastAll(payloadObj) {
  const str = JSON.stringify(payloadObj);
  wss.clients.forEach((client) => {
    if (client.readyState === WebSocket.OPEN) {
      client.send(str);
    }
  });
}

const wss = new WebSocket.Server({ server });

wss.on('connection', (ws) => {
  ws.room = null;
  ws.nickname = 'Гость';
  ws.isAlive = true;

  ws.on('pong', () => {
    ws.isAlive = true;
  });

  ws.on('message', (raw) => {
    let payload;
    try {
      payload = JSON.parse(raw.toString());
    } catch (_) {
      return;
    }
    if (!payload || typeof payload !== 'object') return;

    if (payload.type === 'ping') {
      if (ws.readyState === WebSocket.OPEN) {
        ws.send(JSON.stringify({ type: 'pong' }));
      }
      return;
    }

    if (payload.type === 'join' && typeof payload.room === 'string') {
      const roomId = payload.room.trim();
      if (!roomId) return;

      ws.room = roomId;
      if (typeof payload.nickname === 'string' && payload.nickname.trim()) {
        ws.nickname = payload.nickname.trim();
      }

      if (!store.rooms.some((r) => r.id === roomId)) {
        store.rooms.push({
          id: roomId,
          name:
            typeof payload.roomName === 'string' && payload.roomName.trim()
              ? payload.roomName.trim()
              : roomId,
        });
        saveStore();
      }

      const history = getRoomMessages(roomId);
      ws.send(
        JSON.stringify({
          type: 'history',
          room: roomId,
          messages: history,
        })
      );
      return;
    }

    if (payload.type === 'create_room' && typeof payload.room === 'string') {
      const roomId = payload.room.trim();
      const name =
        typeof payload.name === 'string' && payload.name.trim()
          ? payload.name.trim()
          : roomId;
      if (!roomId) return;

      if (!store.rooms.some((r) => r.id === roomId)) {
        store.rooms.push({ id: roomId, name });
        getRoomMessages(roomId);
        saveStore();
      }
      broadcastAll({ type: 'room_created', room: { id: roomId, name } });
      return;
    }

    if (payload.type === 'typing') {
      const targetRoom = payload.room || ws.room;
      if (!targetRoom) return;
      broadcastToRoom(
        targetRoom,
        {
          type: 'typing',
          room: targetRoom,
          sender: payload.sender || ws.nickname,
        },
        ws
      );
      return;
    }

    if (payload.type === 'message') {
      const targetRoom = (payload.room || ws.room || '').trim();
      const text = typeof payload.text === 'string' ? payload.text.trim() : '';
      if (!targetRoom || !text) return;

      const msg = {
        id:
          typeof payload.id === 'string' && payload.id.trim()
            ? payload.id.trim()
            : `${Date.now()}_${Math.random().toString(36).slice(2, 7)}`,
        type: 'message',
        room: targetRoom,
        sender: payload.sender || ws.nickname || 'Аноним',
        text,
        time: payload.time || '',
        replyTo: payload.replyTo || null,
        reactions: {},
        edited: false,
      };

      const history = getRoomMessages(targetRoom);
      history.push(msg);
      if (history.length > MAX_HISTORY) {
        history.shift();
      }
      saveStore();

      broadcastToRoom(targetRoom, msg);
      return;
    }

    if (payload.type === 'edit') {
      const targetRoom = (payload.room || ws.room || '').trim();
      const msgId = payload.id;
      const newText = typeof payload.text === 'string' ? payload.text.trim() : '';
      if (!targetRoom || !msgId || !newText) return;

      const history = getRoomMessages(targetRoom);
      const target = history.find((m) => m.id === msgId);
      if (target) {
        target.text = newText;
        target.edited = true;
        saveStore();
      }

      broadcastToRoom(targetRoom, {
        type: 'edit',
        room: targetRoom,
        id: msgId,
        text: newText,
      });
      return;
    }

    if (payload.type === 'delete') {
      const targetRoom = (payload.room || ws.room || '').trim();
      const msgId = payload.id;
      if (!targetRoom || !msgId) return;

      const history = getRoomMessages(targetRoom);
      store.messagesByRoom[targetRoom] = history.filter((m) => m.id !== msgId);
      saveStore();

      broadcastToRoom(targetRoom, {
        type: 'delete',
        room: targetRoom,
        id: msgId,
      });
      return;
    }

    if (payload.type === 'reaction') {
      const targetRoom = (payload.room || ws.room || '').trim();
      const msgId = payload.id;
      const emoji = payload.emoji;
      const user = payload.user || ws.nickname || 'Аноним';
      if (!targetRoom || !msgId || !emoji) return;

      const history = getRoomMessages(targetRoom);
      const target = history.find((m) => m.id === msgId);
      let updatedReactions = {};

      if (target) {
        if (!target.reactions || typeof target.reactions !== 'object') {
          target.reactions = {};
        }
        const currentList = Array.isArray(target.reactions[emoji])
          ? target.reactions[emoji]
          : [];
        if (currentList.includes(user)) {
          target.reactions[emoji] = currentList.filter((u) => u !== user);
          if (target.reactions[emoji].length === 0) {
            delete target.reactions[emoji];
          }
        } else {
          target.reactions[emoji] = [...currentList, user];
        }
        updatedReactions = target.reactions;
        saveStore();
      }

      broadcastToRoom(targetRoom, {
        type: 'reaction',
        room: targetRoom,
        id: msgId,
        reactions: updatedReactions,
      });
    }
  });
});

const interval = setInterval(() => {
  wss.clients.forEach((ws) => {
    if (ws.isAlive === false) {
      return ws.terminate();
    }
    ws.isAlive = false;
    ws.ping();
  });
}, 25000);

wss.on('close', () => clearInterval(interval));

server.listen(PORT, () => {
  console.log(`HTTP + WebSocket сервер запущен на порту ${PORT}`);
});
