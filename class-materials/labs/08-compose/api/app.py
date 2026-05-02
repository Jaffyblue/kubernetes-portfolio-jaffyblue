import os
from flask import Flask, jsonify
app = Flask(__name__)

@app.get("/")
def hello():
    return jsonify(greeting=os.environ.get("GREETING", "hi"),
                   target=os.environ.get("TARGET", "world"))

@app.get("/health")
def health():
    return "ok\n", 200

if __name__ == "__main__":
    app.run(host="0.0.0.0", port=8080)
