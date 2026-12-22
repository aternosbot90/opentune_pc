import json
import math
import os
import re
from collections import Counter, defaultdict

def tokenize(text):
    clean = re.sub(r"[^a-z0-9\u0900-\u097F\s]", " ", text.lower())
    words = [w for w in clean.split() if w]
    grams = list(words)
    for i in range(len(words) - 1):
        grams.append(f"{words[i]}_{words[i+1]}")
    # Character 3-grams for Hinglish spelling tolerance
    joined = " ".join(words)
    for i in range(max(0, len(joined) - 2)):
        grams.append(f"c:{joined[i:i+3]}")
    return grams

def load_jsonl(path):
    rows = []
    with open(path, "r", encoding="utf-8") as f:
        for line in f:
            if line.strip():
                rows.append(json.loads(line))
    return rows

def train_nb_tfidf(train_rows):
    doc_freq = Counter()
    class_counts = Counter()
    class_term_weights = defaultdict(Counter)
    total_docs = len(train_rows)

    tokenized_docs = []
    for r in train_rows:
        tokens = tokenize(r["user"])
        tokenized_docs.append((r["intent"], tokens))
        class_counts[r["intent"]] += 1
        for tok in set(tokens):
            doc_freq[tok] += 1

    idf = {tok: math.log((1 + total_docs) / (1 + df)) + 1.0 for tok, df in doc_freq.items()}
    class_norms = {}

    for intent, tokens in tokenized_docs:
        tf = Counter(tokens)
        for tok, cnt in tf.items():
            class_term_weights[intent][tok] += (1 + math.log(cnt)) * idf.get(tok, 1.0)

    centroids = {}
    for intent, vec in class_term_weights.items():
        norm = math.sqrt(sum(v * v for v in vec.values())) or 1.0
        centroids[intent] = {k: round(v / norm, 5) for k, v in vec.items() if v / norm > 0.005}
        class_norms[intent] = norm

    return {"idf": {k: round(v, 4) for k, v in idf.items()}, "centroids": centroids, "intents": sorted(class_counts.keys())}

def predict(model, text):
    tokens = tokenize(text)
    tf = Counter(tokens)
    q_vec = {}
    for tok, cnt in tf.items():
        if tok in model["idf"]:
            q_vec[tok] = (1 + math.log(cnt)) * model["idf"][tok]
    q_norm = math.sqrt(sum(v * v for v in q_vec.values())) or 1.0
    best_intent = "unknown"
    best_score = -1.0
    for intent, c_vec in model["centroids"].items():
        dot = sum(q_vec[k] * c_vec[k] for k in q_vec if k in c_vec) / q_norm
        if dot > best_score:
            best_score = dot
            best_intent = intent
    return best_intent, round(best_score, 3)

if __name__ == "__main__":
    base = os.path.dirname(os.path.abspath(__file__))
    train_rows = load_jsonl(os.path.join(base, "opentune_train.jsonl"))
    eval_rows = load_jsonl(os.path.join(base, "opentune_eval.jsonl"))

    model = train_nb_tfidf(train_rows)
    correct = 0
    for r in eval_rows:
        pred, _ = predict(model, r["user"])
        if pred == r["intent"]:
            correct += 1
    acc = (correct / len(eval_rows)) * 100.0

    out_path = os.path.join(base, "opentune_mini_weights.json")
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(model, f, ensure_ascii=False)

    # Publish the trained model pack to Web, Desktop & Android assets
    from generate_dataset import INTENT_TEMPLATES
    intent_meta = {
        k: {"action": v["action"], "reply": v["replies"][0]}
        for k, v in INTENT_TEMPLATES.items()
    }
    pack = {
        "version": "2.1.0",
        "name": "OpenTune Mini v2 (Instant Trained Intent + Search)",
        "sizeLimitMb": 100,
        "accuracyPct": round(acc, 2),
        "trainExamples": len(train_rows),
        "evalExamples": len(eval_rows),
        "intentMeta": intent_meta,
        **model,
    }
    targets = [
        os.path.abspath(os.path.join(base, "..", "web", "public", "models", "opentune-mini-v2.json")),
        os.path.abspath(os.path.join(base, "..", "desktop", "opentune-mini-v2.json")),
        os.path.abspath(os.path.join(base, "..", "app", "src", "main", "assets", "opentune-mini-v2.json")),
    ]
    for target_path in targets:
        os.makedirs(os.path.dirname(target_path), exist_ok=True)
        with open(target_path, "w", encoding="utf-8") as f:
            json.dump(pack, f, ensure_ascii=False)

    web_model_path = targets[0]
    size_kb = os.path.getsize(web_model_path) / 1024.0
    print(f"Trained OpenTune Mini Intent Model -> {out_path} ({size_kb:.1f} KB)")
    print(f"Published downloadable model pack -> {', '.join(targets)}")
    print(f"Eval Accuracy: {correct}/{len(eval_rows)} ({acc:.2f}%)")

    samples = [
        "bhai gaana roko zara",
        "agla gaana lagao yaar",
        "helmet on play something",
        "kya haal hai",
        "awaaz kam karo please",
        "play Chaleya by Arijit Singh",
        "search internet for weather today",
        "search song 295",
        "tell me a joke",
    ]
    print("\nLive Inference Samples:")
    for s in samples:
        intent, conf = predict(model, s)
        print(f"  \"{s}\" -> {intent} (score={conf})")
