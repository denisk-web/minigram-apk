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
from kivy.app import App
from kivy.uix.widget import Widget
from kivy.clock import Clock
from jnius import autoclass
from android.runnable import run_on_ui_thread

WebView = autoclass('android.webkit.WebView')
WebViewClient = autoclass('android.webkit.WebViewClient')
activity = autoclass('org.kivy.android.PythonActivity').mActivity

class WebViewApp(App):
    def build(self):
        Clock.schedule_once(self.create_webview, 0)
        return Widget()

    @run_on_ui_thread
    def create_webview(self, *args):
        webview = WebView(activity)
        settings = webview.getSettings()
        settings.setJavaScriptEnabled(True)
        settings.setDomStorageEnabled(True) # Важно для сохранения имени в localStorage
        webview.setWebViewClient(WebViewClient())
        activity.setContentView(webview)
        
        # https://calgv-31-22-93-6.run.pinggy-free.link
        webview.loadUrl('http://127.0.0.1:5000')

if __name__ == '__main__':
    WebViewApp().run()

