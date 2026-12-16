import os
import sqlite3
from flask import Flask, render_template
from flask_socketio import SocketIO, emit

app = Flask(__name__)
app.config['SECRET_KEY'] = 'tg_clone_secret'
socketio = SocketIO(app, cors_allowed_origins="*")

DB_PATH = 'chat.db'

def init_db():
    conn = sqlite3.connect(DB_PATH)
    c = conn.cursor()
    c.execute('''CREATE TABLE IF NOT EXISTS messages
                 (id INTEGER PRIMARY KEY AUTOINCREMENT, user TEXT, text TEXT, time TEXT)''')
    conn.commit()
    conn.close()

@app.route('/')
def index():
    return render_template('index.html')

@socketio.on('connect')
def handle_connect():
    conn = sqlite3.connect(DB_PATH)
    c = conn.cursor()
    c.execute("SELECT user, text, time FROM messages ORDER BY id ASC LIMIT 50")
    history = [{'user': r[0], 'text': r[1], 'time': r[2]} for r in c.fetchall()]
    conn.close()
    emit('load_history', history)

@socketio.on('send_message')
def handle_message(data):
    conn = sqlite3.connect(DB_PATH)
    c = conn.cursor()
    c.execute("INSERT INTO messages (user, text, time) VALUES (?, ?, ?)",
              (data['user'], data['text'], data['time']))
    conn.commit()
    conn.close()
    emit('new_message', data, broadcast=True)

if __name__ == '__main__':
    init_db()
    socketio.run(app, host='0.0.0.0', port=5000)
