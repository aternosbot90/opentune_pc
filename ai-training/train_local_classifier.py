import json
import math
import os
import re
from collections import Counter, defaultdict

TOKEN_RE = re.compile(r"[^a-z0-9\u0900-\u097F\s]")

def tokenize(text):
    clean = TOKEN_RE.sub(" ", text.lower())
    words = clean.split()
    grams = list(words)
    for i in range(len(words) - 1):
        grams.append(f"{words[i]}_{words[i+1]}")
    joined = " ".join(words)
    for i in range(max(0, len(joined) - 2)):
        grams.append(f"c:{joined[i:i+3]}")
    return grams

def stream_jsonl(path):
    with open(path, "r", encoding="utf-8") as f:
        for line in f:
            s = line.strip()
            if s:
                yield json.loads(s)

def train_nb_tfidf_streaming(train_path, min_df=5, top_k_per_intent=350):
    doc_freq = Counter()
    class_counts = Counter()
    total_docs = 0

    # Pass 1: document frequency across 1M+ streamed rows
    for r in stream_jsonl(train_path):
        tokens = set(tokenize(r["user"]))
        class_counts[r["intent"]] += 1
        total_docs += 1
        for tok in tokens:
            doc_freq[tok] += 1

    idf = {
        tok: math.log((1 + total_docs) / (1 + df)) + 1.0
        for tok, df in doc_freq.items()
        if df >= min_df
    }

    # Pass 2: accumulate TF-IDF centroids
    class_term_weights = defaultdict(Counter)
    for r in stream_jsonl(train_path):
        intent = r["intent"]
        tf = Counter(tokenize(r["user"]))
        vec = class_term_weights[intent]
        for tok, cnt in tf.items():
            tok_idf = idf.get(tok)
            if tok_idf is not None:
                vec[tok] += (1.0 + math.log(cnt)) * tok_idf

    centroids = {}
    used_tokens = set()
    for intent, vec in class_term_weights.items():
        norm = math.sqrt(sum(v * v for v in vec.values())) or 1.0
        top_items = sorted(
            ((k, v / norm) for k, v in vec.items() if (v / norm) > 0.005),
            key=lambda kv: kv[1],
            reverse=True,
        )[:top_k_per_intent]
        centroids[intent] = {k: round(val, 5) for k, val in top_items}
        for k, _ in top_items:
            used_tokens.add(k)

    pruned_idf = {k: round(idf[k], 4) for k in used_tokens if k in idf}
    return {
        "idf": pruned_idf,
        "centroids": centroids,
        "intents": sorted(class_counts.keys()),
    }, total_docs

def predict(model, text):
    tokens = tokenize(text)
    tf = Counter(tokens)
    q_vec = {}
    idf = model["idf"]
    for tok, cnt in tf.items():
        w_idf = idf.get(tok)
        if w_idf is not None:
            q_vec[tok] = (1.0 + math.log(cnt)) * w_idf
    q_norm = math.sqrt(sum(v * v for v in q_vec.values())) or 1.0
    best_intent = "unknown"
    best_score = -1.0
    for intent, c_vec in model["centroids"].items():
        dot = sum(v * c_vec[k] for k, v in q_vec.items() if k in c_vec) / q_norm
        if dot > best_score:
            best_score = dot
            best_intent = intent
    return best_intent, round(best_score, 3)

if __name__ == "__main__":
    base = os.path.dirname(os.path.abspath(__file__))
    train_path = os.path.join(base, "opentune_train.jsonl")
    eval_path = os.path.join(base, "opentune_eval.jsonl")

    model, train_total = train_nb_tfidf_streaming(train_path)

    correct = 0
    eval_total = 0
    for idx, r in enumerate(stream_jsonl(eval_path)):
        if idx >= 25000:
            break
        pred, _ = predict(model, r["user"])
        if pred == r["intent"]:
            correct += 1
        eval_total += 1
    acc = (correct / max(1, eval_total)) * 100.0

    out_path = os.path.join(base, "opentune_mini_weights.json")
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(model, f, ensure_ascii=False)

    from generate_dataset import INTENT_TEMPLATES
    intent_meta = {
        k: {"action": v["action"], "reply": v["replies"][0]}
        for k, v in INTENT_TEMPLATES.items()
    }
    pack = {
        "version": "2.2.0",
        "name": "OpenTune Mini v2 (1M+ Trained Instant Intent + Search)",
        "sizeLimitMb": 100,
        "accuracyPct": round(acc, 2),
        "trainExamples": train_total,
        "evalExamples": eval_total,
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

    size_kb = os.path.getsize(targets[0]) / 1024.0
    print(f"Trained on {train_total:,} examples -> {out_path} ({size_kb:.1f} KB)")
    print(f"Published model pack -> {', '.join(targets)}")
    print(f"Eval Accuracy (sample {eval_total:,}): {correct:,}/{eval_total:,} ({acc:.2f}%)")

    samples = [
        "bhai gaana roko zara",
        "reusme the song",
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
