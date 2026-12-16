from flask import Flask, request, jsonify
from flask_cors import CORS
from google import genai
from dotenv import load_dotenv
import logging
import os

load_dotenv()

app = Flask(__name__)
CORS(app)

client = genai.Client(
    api_key=os.getenv("GEMINI_API_KEY")
)

@app.route("/")
def home():
    return "AI Personal Assistant Backend Running"

@app.route("/chat", methods=["POST"])
def chat():
    data = request.get_json(silent=True)
    if not isinstance(data, dict):
        return jsonify({"error": "Request body must be a JSON object."}), 400

    user_message = data.get("message")
    if not isinstance(user_message, str) or not user_message.strip():
        return jsonify({"error": "A non-empty message is required."}), 400

    try:
        response = client.models.generate_content(
            model="gemini-2.5-flash",
            contents=user_message.strip()
        )
        if not response.text:
            logging.error("Assistant provider returned an empty response.")
            return jsonify({"error": "The assistant returned an empty response."}), 502

        return jsonify({
            "reply": response.text
        })
    except Exception:
        logging.exception("Assistant provider request failed.")
        return jsonify({
            "error": "The assistant could not complete the request."
        }), 502

if __name__ == "__main__":
    app.run(debug=False)