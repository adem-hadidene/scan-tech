from flask import Flask, request, jsonify
import torch
import io
from PIL import Image
import base64
import datetime
import json
import os
from ultralytics import YOLO

# ===========================
# Load YOLO Model
# ===========================
# Update the path to your YOLO model file
MODEL_PATH = r'C:\Users\ASUS\Desktop\adem\yolo\data kemla\scan-tech-master\my_model.pt'
model = YOLO(MODEL_PATH)

app = Flask(__name__)

# ===========================
# Definitions for each class
# ===========================
definitions = {
    "led bleu": "A blue LED is a light-emitting diode that produces blue light when an electric current passes through it.",
    "led vert": "A green LED is a light-emitting diode that produces green light when an electric current passes through it.",
    "led rouge": "A red LED is a light-emitting diode that produces red light when an electric current passes through it.",
    "condesateur": "A capacitor is an electronic component that stores and releases electrical energy in a circuit. It consists of two conductive plates separated by an insulating material (dielectric). When a voltage is applied, electric charge builds up on the plates, creating an electric field between them.",
    "resistance 2.2 kilo ohm": "A 2.2 kilo ohm resistor is a passive electronic component that resists the flow of electric current, providing a specific resistance value of 2.2 kilo ohms.",
    "resistance 20 kilo ohm": "A 20 kilo ohm resistor is a passive electronic component that resists the flow of electric current, providing a specific resistance value of 20 kilo ohms.",
    "resistance 220 kilo ohm": "A 220 kilo ohm resistor is a passive electronic component that resists the flow of electric current, providing a specific resistance value of 220 kilo ohms."
}

# ===========================
# History management
# ===========================
HISTORY_FILE = 'detection_history.json'

def load_history():
    if os.path.exists(HISTORY_FILE):
        with open(HISTORY_FILE, 'r') as f:
            return json.load(f)
    return []

def save_history(history):
    with open(HISTORY_FILE, 'w') as f:
        json.dump(history, f, indent=2)

detection_history = load_history()

# ===========================
# Image decoding
# ===========================
def decode_image(base64_str):
    img_bytes = base64.b64decode(base64_str)
    img = Image.open(io.BytesIO(img_bytes)).convert("RGB")
    return img

# ===========================
# Prediction endpoint
# ===========================
@app.route('/predict', methods=['POST'])
def predict():
    data = request.get_json()

    if not data or 'image' not in data:
        return jsonify({"error": "No image provided"}), 400

    try:
        img = decode_image(data['image'])
    except Exception as e:
        return jsonify({"error": "Invalid image data", "details": str(e)}), 400

    results = model(img)
    result = results[0]

    detections = []
    boxes = result.boxes

    if boxes is not None and boxes.data.numel() > 0:
        for box in boxes.data.tolist():
            xmin, ymin, xmax, ymax, conf, cls = box
        
        # Only keep detections with confidence >= 0.4
            if conf >= 0.5:
                class_idx = int(cls)
                label = model.names[class_idx] if hasattr(model, 'names') else str(class_idx)
                definition = definitions.get(label, "No definition available.")
                detections.append({
                    'label': label,
                    'confidence': round(conf, 2),
                    'definition': definition,
                    'box': {
                        'xmin': round(xmin, 1),
                        'ymin': round(ymin, 1),
                        'xmax': round(xmax, 1),
                        'ymax': round(ymax, 1)
                    }
                })


    # Save to history with timestamp
    detection_history.append({
        'detections': detections,
        'timestamp': str(datetime.datetime.now())
    })
    save_history(detection_history)

    return jsonify({'detections': detections})

# ===========================
# History endpoint
# ===========================
@app.route('/history', methods=['GET'])
def get_history():
    return jsonify({'history': detection_history})

# ===========================
# Run server
# ===========================
if __name__ == '__main__':
    # Use '0.0.0.0' to allow devices on the same Wi-Fi to access your PC's IP
    app.run(host='0.0.0.0', port=5000, debug=True)
